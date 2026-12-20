USE GitHosting;
GO
SET NOCOUNT ON;
GO
CREATE SCHEMA hosting;
GO

CREATE TABLE hosting.permission_levels (
    permission varchar(10) NOT NULL CONSTRAINT permission_levels_pkey PRIMARY KEY,
    level tinyint NOT NULL CONSTRAINT permission_levels_level_key UNIQUE
);
INSERT INTO hosting.permission_levels (permission, level)
VALUES ('read', 1), ('triage', 2), ('write', 3), ('maintain', 4), ('admin', 5);
GO

CREATE FUNCTION hosting.is_valid_ref_name (@name varchar(8000))
RETURNS bit
WITH SCHEMABINDING
AS
BEGIN
    RETURN CASE
        WHEN @name IS NOT NULL
         AND LEN(@name) BETWEEN 1 AND 255
         AND DATALENGTH(@name) = LEN(@name)
         AND @name COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^-A-Za-z0-9._/]%'
         AND @name NOT LIKE '/%' AND @name NOT LIKE '%/' AND @name NOT LIKE '%//%'
         AND @name NOT LIKE '%..%' AND @name NOT LIKE '-%' AND @name NOT LIKE '.%'
         AND @name NOT LIKE '%/.%' AND @name NOT LIKE '%.lock'
        THEN 1 ELSE 0 END;
END;
GO

CREATE FUNCTION hosting.glob_matches (@name varchar(255), @pattern varchar(255))
RETURNS bit
WITH SCHEMABINDING
AS
BEGIN
    IF @name IS NULL OR @pattern IS NULL RETURN NULL;
    DECLARE @like varchar(1300) =
        REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
            @pattern, '\', '\\'), '%', '\%'), '_', '\_'), '[', '\['), '*', '%'), '?', '_');
    RETURN CASE WHEN @name COLLATE Latin1_General_100_BIN2 LIKE @like COLLATE Latin1_General_100_BIN2 ESCAPE '\'
                THEN 1 ELSE 0 END;
END;
GO

CREATE TABLE hosting.accounts (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT accounts_pkey PRIMARY KEY,
    login nvarchar(39) NOT NULL,
    kind varchar(12) NOT NULL,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    deleted_at datetime2(3) NULL,
    CONSTRAINT accounts_login_key UNIQUE (login),
    CONSTRAINT accounts_id_kind_key UNIQUE (id, kind),
    CONSTRAINT accounts_kind_ok CHECK (kind IN ('user', 'organization')),
    CONSTRAINT accounts_login_format CHECK (
            LEN(login) >= 1 AND DATALENGTH(login) = 2 * LEN(login)
        AND login COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^A-Za-z0-9-]%'
        AND login NOT LIKE N'-%' AND login NOT LIKE N'%-' AND login NOT LIKE N'%--%')
);
GO

CREATE TABLE hosting.users (
    id bigint NOT NULL CONSTRAINT users_pkey PRIMARY KEY,
    account_kind varchar(12) NOT NULL DEFAULT 'user' CONSTRAINT users_kind_is_user CHECK (account_kind = 'user'),
    display_name nvarchar(255) NOT NULL DEFAULT N'',
    is_site_admin bit NOT NULL DEFAULT 0,
    CONSTRAINT users_account_fk FOREIGN KEY (id, account_kind)
        REFERENCES hosting.accounts (id, kind) ON DELETE CASCADE
);
GO

CREATE TABLE hosting.organizations (
    id bigint NOT NULL CONSTRAINT organizations_pkey PRIMARY KEY,
    account_kind varchar(12) NOT NULL DEFAULT 'organization' CONSTRAINT organizations_kind_is_org CHECK (account_kind = 'organization'),
    display_name nvarchar(255) NOT NULL DEFAULT N'',
    base_permission varchar(10) NULL CONSTRAINT organizations_base_permission_fk REFERENCES hosting.permission_levels (permission),
    CONSTRAINT organizations_account_fk FOREIGN KEY (id, account_kind)
        REFERENCES hosting.accounts (id, kind) ON DELETE CASCADE
);
GO

CREATE TABLE hosting.user_emails (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT user_emails_pkey PRIMARY KEY,
    user_id bigint NOT NULL CONSTRAINT user_emails_user_fk REFERENCES hosting.users (id) ON DELETE CASCADE,
    email nvarchar(254) NOT NULL,
    is_primary bit NOT NULL DEFAULT 0,
    verified_at datetime2(3) NULL,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT user_emails_email_key UNIQUE (email),
    CONSTRAINT user_emails_email_format CHECK (
            email LIKE N'_%@_%._%' AND email NOT LIKE N'%@%@%'
        AND email NOT LIKE N'%[ ' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%')
);
CREATE INDEX user_emails_user_idx ON hosting.user_emails (user_id);

CREATE UNIQUE INDEX user_emails_one_primary_idx ON hosting.user_emails (user_id) WHERE is_primary = 1;
GO

CREATE TABLE hosting.org_memberships (
    org_id bigint NOT NULL CONSTRAINT org_memberships_org_fk REFERENCES hosting.organizations (id) ON DELETE CASCADE,
    user_id bigint NOT NULL CONSTRAINT org_memberships_user_fk REFERENCES hosting.users (id),
    role varchar(10) NOT NULL DEFAULT 'member' CONSTRAINT org_memberships_role_ok CHECK (role IN ('member', 'owner')),
    joined_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT org_memberships_pkey PRIMARY KEY (org_id, user_id)
);
CREATE INDEX org_memberships_user_idx ON hosting.org_memberships (user_id);
GO

CREATE TABLE hosting.teams (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT teams_pkey PRIMARY KEY,
    org_id bigint NOT NULL CONSTRAINT teams_org_fk REFERENCES hosting.organizations (id) ON DELETE CASCADE,
    slug nvarchar(100) NOT NULL,
    name nvarchar(255) NOT NULL,
    description nvarchar(max) NOT NULL DEFAULT N'',
    parent_team_id bigint NULL,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT teams_org_slug_key UNIQUE (org_id, slug),
    CONSTRAINT teams_org_id_key UNIQUE (org_id, id),
    CONSTRAINT teams_slug_format CHECK (
            DATALENGTH(slug) = 2 * LEN(slug)
        AND slug COLLATE Latin1_General_100_BIN2 LIKE N'[a-z0-9]%'
        AND slug COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^a-z0-9-]%'),
    CONSTRAINT teams_not_own_parent CHECK (parent_team_id <> id),
    CONSTRAINT teams_parent_fk FOREIGN KEY (org_id, parent_team_id) REFERENCES hosting.teams (org_id, id)
);
CREATE INDEX teams_parent_idx ON hosting.teams (parent_team_id) WHERE parent_team_id IS NOT NULL;
GO

CREATE TABLE hosting.team_members (
    team_id bigint NOT NULL,
    user_id bigint NOT NULL,
    org_id bigint NOT NULL,
    role varchar(10) NOT NULL DEFAULT 'member' CONSTRAINT team_members_role_ok CHECK (role IN ('member', 'maintainer')),
    joined_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT team_members_pkey PRIMARY KEY (team_id, user_id),
    CONSTRAINT team_members_team_fk FOREIGN KEY (org_id, team_id)
        REFERENCES hosting.teams (org_id, id) ON DELETE CASCADE,
    CONSTRAINT team_members_org_member_fk FOREIGN KEY (org_id, user_id)
        REFERENCES hosting.org_memberships (org_id, user_id)
);
CREATE INDEX team_members_user_idx ON hosting.team_members (user_id);
CREATE INDEX team_members_org_user_idx ON hosting.team_members (org_id, user_id);
GO

CREATE FUNCTION hosting.user_team_ids (@user_id bigint)
RETURNS TABLE
WITH SCHEMABINDING
AS RETURN
    WITH t (id) AS (
        SELECT tm.team_id FROM hosting.team_members tm WHERE tm.user_id = @user_id
        UNION ALL
        SELECT tt.parent_team_id
        FROM hosting.teams tt JOIN t ON tt.id = t.id
        WHERE tt.parent_team_id IS NOT NULL
    )
    SELECT DISTINCT id AS team_id FROM t;
GO

CREATE TABLE hosting.repo_networks (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT repo_networks_pkey PRIMARY KEY,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

CREATE TABLE hosting.repositories (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT repositories_pkey PRIMARY KEY,
    network_id bigint NOT NULL CONSTRAINT repositories_network_fk REFERENCES hosting.repo_networks (id),
    owner_id bigint NOT NULL,
    owner_kind varchar(12) NOT NULL,
    name nvarchar(100) NOT NULL,
    description nvarchar(max) NOT NULL DEFAULT N'',
    visibility varchar(10) NOT NULL DEFAULT 'public',
    default_branch varchar(255) COLLATE Latin1_General_100_BIN2 NOT NULL DEFAULT 'main',
    is_archived bit NOT NULL DEFAULT 0,
    parent_repo_id bigint NULL,
    star_count int NOT NULL DEFAULT 0,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT repositories_owner_name_key UNIQUE (owner_id, name),
    CONSTRAINT repositories_network_id_key UNIQUE (network_id, id),
    CONSTRAINT repositories_id_network_key UNIQUE (id, network_id),
    CONSTRAINT repositories_id_owner_key UNIQUE (id, owner_id),
    CONSTRAINT repositories_visibility_ok CHECK (visibility IN ('public', 'internal', 'private')),
    CONSTRAINT repositories_name_format CHECK (
            DATALENGTH(name) = 2 * LEN(name) AND LEN(name) >= 1
        AND name COLLATE Latin1_General_100_BIN2 NOT LIKE N'%[^-A-Za-z0-9._]%'
        AND name NOT IN (N'.', N'..')),
    CONSTRAINT repositories_default_branch_valid CHECK (hosting.is_valid_ref_name(default_branch) = 1),
    CONSTRAINT repositories_star_count_ok CHECK (star_count >= 0),
    CONSTRAINT repositories_internal_needs_org CHECK (visibility <> 'internal' OR owner_kind = 'organization'),
    CONSTRAINT repositories_not_own_fork CHECK (parent_repo_id <> id),
    CONSTRAINT repositories_owner_fk FOREIGN KEY (owner_id, owner_kind) REFERENCES hosting.accounts (id, kind),
    CONSTRAINT repositories_parent_fk FOREIGN KEY (network_id, parent_repo_id) REFERENCES hosting.repositories (network_id, id)
);
CREATE INDEX repositories_parent_idx ON hosting.repositories (parent_repo_id) WHERE parent_repo_id IS NOT NULL;
GO

CREATE TABLE hosting.repository_counters (
    repo_id bigint NOT NULL CONSTRAINT repository_counters_pkey PRIMARY KEY CONSTRAINT repository_counters_repo_fk REFERENCES hosting.repositories (id) ON DELETE CASCADE,
    last_issue_number int NOT NULL DEFAULT 0 CONSTRAINT repository_counters_ok CHECK (last_issue_number >= 0)
);
GO

CREATE TABLE hosting.repository_collaborators (
    repo_id bigint NOT NULL CONSTRAINT repository_collaborators_repo_fk REFERENCES hosting.repositories (id) ON DELETE CASCADE,
    user_id bigint NOT NULL CONSTRAINT repository_collaborators_user_fk REFERENCES hosting.users (id) ON DELETE CASCADE,
    permission varchar(10) NOT NULL CONSTRAINT repository_collaborators_permission_fk REFERENCES hosting.permission_levels (permission),
    added_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT repository_collaborators_pkey PRIMARY KEY (repo_id, user_id)
);
CREATE INDEX repository_collaborators_user_idx ON hosting.repository_collaborators (user_id);
GO

CREATE TABLE hosting.team_repository_grants (
    team_id bigint NOT NULL,
    repo_id bigint NOT NULL,
    org_id bigint NOT NULL,
    permission varchar(10) NOT NULL CONSTRAINT team_repository_grants_permission_fk REFERENCES hosting.permission_levels (permission),
    granted_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT team_repository_grants_pkey PRIMARY KEY (team_id, repo_id),
    CONSTRAINT team_repository_grants_team_fk FOREIGN KEY (org_id, team_id)
        REFERENCES hosting.teams (org_id, id) ON DELETE CASCADE,
    CONSTRAINT team_repository_grants_repo_fk FOREIGN KEY (repo_id, org_id)
        REFERENCES hosting.repositories (id, owner_id) ON DELETE CASCADE
);
CREATE INDEX team_repository_grants_repo_idx ON hosting.team_repository_grants (repo_id);
GO

CREATE TABLE hosting.stars (
    user_id bigint NOT NULL CONSTRAINT stars_user_fk REFERENCES hosting.users (id) ON DELETE CASCADE,
    repo_id bigint NOT NULL CONSTRAINT stars_repo_fk REFERENCES hosting.repositories (id) ON DELETE CASCADE,
    starred_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT stars_pkey PRIMARY KEY (user_id, repo_id)
);
CREATE INDEX stars_repo_idx ON hosting.stars (repo_id);
GO

CREATE TABLE hosting.commits (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT commits_pkey PRIMARY KEY,
    network_id bigint NOT NULL CONSTRAINT commits_network_fk REFERENCES hosting.repo_networks (id) ON DELETE CASCADE,
    sha char(40) COLLATE Latin1_General_100_BIN2 NOT NULL CONSTRAINT commits_sha_format CHECK (sha NOT LIKE '%[^0-9a-f]%'),
    generation int NOT NULL CONSTRAINT commits_generation_ok CHECK (generation >= 1),
    author_name nvarchar(400) NOT NULL,
    author_email nvarchar(400) NOT NULL,
    authored_at datetime2(3) NOT NULL,
    committer_name nvarchar(400) NOT NULL,
    committer_email nvarchar(400) NOT NULL,
    committed_at datetime2(3) NOT NULL,
    message nvarchar(max) NOT NULL,
    author_user_id bigint NULL CONSTRAINT commits_author_user_fk REFERENCES hosting.users (id) ON DELETE SET NULL,
    imported_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT commits_network_sha_key UNIQUE (network_id, sha),
    CONSTRAINT commits_id_network_key UNIQUE (id, network_id)
);
CREATE INDEX commits_author_user_idx ON hosting.commits (author_user_id) WHERE author_user_id IS NOT NULL;
GO

CREATE TABLE hosting.commit_parents (
    commit_id bigint NOT NULL,
    position smallint NOT NULL CONSTRAINT commit_parents_position_ok CHECK (position >= 1),
    network_id bigint NOT NULL,
    parent_id bigint NOT NULL,
    CONSTRAINT commit_parents_pkey PRIMARY KEY CLUSTERED (commit_id, position),
    CONSTRAINT commit_parents_no_duplicate UNIQUE (commit_id, parent_id),
    CONSTRAINT commit_parents_not_self CHECK (commit_id <> parent_id),
    CONSTRAINT commit_parents_child_fk FOREIGN KEY (commit_id, network_id)
        REFERENCES hosting.commits (id, network_id) ON DELETE CASCADE,
    CONSTRAINT commit_parents_parent_fk FOREIGN KEY (parent_id, network_id)
        REFERENCES hosting.commits (id, network_id)
);
CREATE INDEX commit_parents_parent_idx ON hosting.commit_parents (parent_id) INCLUDE (commit_id);
GO

CREATE TABLE hosting.paths (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT paths_pkey PRIMARY KEY,
    network_id bigint NOT NULL CONSTRAINT paths_network_fk REFERENCES hosting.repo_networks (id) ON DELETE CASCADE,
    path nvarchar(800) COLLATE Latin1_General_100_BIN2 NOT NULL,
    CONSTRAINT paths_network_path_key UNIQUE (network_id, path),
    CONSTRAINT paths_id_network_key UNIQUE (id, network_id),
    CONSTRAINT paths_format CHECK (LEN(path) >= 1 AND path NOT LIKE N'/%')
);
GO

CREATE TABLE hosting.file_changes (
    commit_id bigint NOT NULL,
    path_id bigint NOT NULL,
    network_id bigint NOT NULL,
    change_type varchar(10) NOT NULL,
    old_path_id bigint NULL,
    additions int NULL,
    deletions int NULL,
    CONSTRAINT file_changes_pkey PRIMARY KEY (commit_id, path_id),
    CONSTRAINT file_changes_change_type_ok CHECK (change_type IN ('added', 'modified', 'deleted', 'renamed', 'copied')),
    CONSTRAINT file_changes_commit_fk FOREIGN KEY (commit_id, network_id)
        REFERENCES hosting.commits (id, network_id) ON DELETE CASCADE,
    CONSTRAINT file_changes_path_fk FOREIGN KEY (path_id, network_id)
        REFERENCES hosting.paths (id, network_id),
    CONSTRAINT file_changes_old_path_fk FOREIGN KEY (old_path_id, network_id)
        REFERENCES hosting.paths (id, network_id),
    CONSTRAINT file_changes_old_path_rule CHECK (
           (change_type IN ('renamed', 'copied') AND old_path_id IS NOT NULL)
        OR (change_type NOT IN ('renamed', 'copied') AND old_path_id IS NULL)),
    CONSTRAINT file_changes_counts_together CHECK (
           (additions IS NULL AND deletions IS NULL) OR (additions IS NOT NULL AND deletions IS NOT NULL)),
    CONSTRAINT file_changes_counts_ok CHECK (additions >= 0 AND deletions >= 0)
);
CREATE INDEX file_changes_path_idx ON hosting.file_changes (path_id, commit_id);
CREATE INDEX file_changes_old_path_idx ON hosting.file_changes (old_path_id) WHERE old_path_id IS NOT NULL;
GO

CREATE TABLE hosting.refs (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT refs_pkey PRIMARY KEY,
    repo_id bigint NOT NULL,
    network_id bigint NOT NULL,
    kind varchar(6) NOT NULL CONSTRAINT refs_kind_ok CHECK (kind IN ('branch', 'tag')),
    name varchar(255) COLLATE Latin1_General_100_BIN2 NOT NULL,
    commit_id bigint NOT NULL,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    updated_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT refs_repo_kind_name_key UNIQUE (repo_id, kind, name),
    CONSTRAINT refs_name_valid CHECK (hosting.is_valid_ref_name(name) = 1),
    CONSTRAINT refs_repo_fk FOREIGN KEY (repo_id, network_id)
        REFERENCES hosting.repositories (id, network_id) ON DELETE CASCADE,
    CONSTRAINT refs_commit_fk FOREIGN KEY (commit_id, network_id)
        REFERENCES hosting.commits (id, network_id)
);
CREATE INDEX refs_commit_idx ON hosting.refs (commit_id);
GO

CREATE TABLE hosting.pushes (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT pushes_pkey PRIMARY KEY,
    repo_id bigint NOT NULL,
    network_id bigint NOT NULL,
    pusher_id bigint NOT NULL CONSTRAINT pushes_pusher_fk REFERENCES hosting.users (id),
    ref_kind varchar(6) NOT NULL CONSTRAINT pushes_ref_kind_ok CHECK (ref_kind IN ('branch', 'tag')),
    ref_name varchar(255) COLLATE Latin1_General_100_BIN2 NOT NULL,
    old_commit_id bigint NULL,
    new_commit_id bigint NULL,
    is_forced bit NOT NULL DEFAULT 0,
    pushed_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT pushes_id_repo_key UNIQUE (id, repo_id),
    CONSTRAINT pushes_something_changed CHECK (old_commit_id IS NOT NULL OR new_commit_id IS NOT NULL),
    CONSTRAINT pushes_ref_name_valid CHECK (hosting.is_valid_ref_name(ref_name) = 1),
    CONSTRAINT pushes_repo_fk FOREIGN KEY (repo_id, network_id)
        REFERENCES hosting.repositories (id, network_id) ON DELETE CASCADE,
    CONSTRAINT pushes_old_commit_fk FOREIGN KEY (old_commit_id, network_id)
        REFERENCES hosting.commits (id, network_id),
    CONSTRAINT pushes_new_commit_fk FOREIGN KEY (new_commit_id, network_id)
        REFERENCES hosting.commits (id, network_id)
);
CREATE INDEX pushes_repo_time_idx ON hosting.pushes (repo_id, pushed_at DESC);
CREATE INDEX pushes_pusher_idx ON hosting.pushes (pusher_id);
CREATE INDEX pushes_old_commit_idx ON hosting.pushes (old_commit_id) WHERE old_commit_id IS NOT NULL;
CREATE INDEX pushes_new_commit_idx ON hosting.pushes (new_commit_id) WHERE new_commit_id IS NOT NULL;
GO

CREATE TABLE hosting.milestones (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT milestones_pkey PRIMARY KEY,
    repo_id bigint NOT NULL CONSTRAINT milestones_repo_fk REFERENCES hosting.repositories (id) ON DELETE CASCADE,
    title nvarchar(200) NOT NULL CONSTRAINT milestones_title_ok CHECK (LEN(title) >= 1),
    description nvarchar(max) NOT NULL DEFAULT N'',
    due_on date NULL,
    state varchar(6) NOT NULL DEFAULT 'open' CONSTRAINT milestones_state_ok CHECK (state IN ('open', 'closed')),
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT milestones_repo_title_key UNIQUE (repo_id, title),
    CONSTRAINT milestones_id_repo_key UNIQUE (id, repo_id)
);
GO

CREATE TABLE hosting.labels (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT labels_pkey PRIMARY KEY,
    repo_id bigint NOT NULL CONSTRAINT labels_repo_fk REFERENCES hosting.repositories (id) ON DELETE CASCADE,
    name nvarchar(50) NOT NULL CONSTRAINT labels_name_ok CHECK (LEN(name) >= 1),
    color char(6) COLLATE Latin1_General_100_BIN2 NOT NULL DEFAULT 'ededed' CONSTRAINT labels_color_ok CHECK (color NOT LIKE '%[^0-9a-f]%'),
    description nvarchar(max) NOT NULL DEFAULT N'',
    CONSTRAINT labels_repo_name_key UNIQUE (repo_id, name),
    CONSTRAINT labels_id_repo_key UNIQUE (id, repo_id)
);
GO

CREATE TABLE hosting.issues (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT issues_pkey PRIMARY KEY,
    repo_id bigint NOT NULL CONSTRAINT issues_repo_fk REFERENCES hosting.repositories (id) ON DELETE CASCADE,
    number int NULL,
    kind varchar(12) NOT NULL DEFAULT 'issue',
    title nvarchar(256) NOT NULL CONSTRAINT issues_title_ok CHECK (LEN(title) >= 1),
    body nvarchar(max) NOT NULL DEFAULT N'',
    author_id bigint NOT NULL CONSTRAINT issues_author_fk REFERENCES hosting.users (id),
    state varchar(6) NOT NULL DEFAULT 'open',
    close_reason varchar(12) NULL,
    closed_at datetime2(3) NULL,
    closed_by_id bigint NULL CONSTRAINT issues_closed_by_fk REFERENCES hosting.users (id),
    milestone_id bigint NULL,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT issues_repo_number_key UNIQUE (repo_id, number),
    CONSTRAINT issues_id_repo_key UNIQUE (id, repo_id),
    CONSTRAINT issues_id_repo_kind_key UNIQUE (id, repo_id, kind),
    CONSTRAINT issues_number_ok CHECK (number IS NOT NULL AND number >= 1),
    CONSTRAINT issues_kind_ok CHECK (kind IN ('issue', 'pull_request')),
    CONSTRAINT issues_state_ok CHECK (state IN ('open', 'closed')),
    CONSTRAINT issues_close_reason_ok CHECK (close_reason IN ('completed', 'not_planned', 'merged')),
    CONSTRAINT issues_closed_fields CHECK (
           (state = 'closed' AND closed_at IS NOT NULL AND close_reason IS NOT NULL)
        OR (state = 'open' AND closed_at IS NULL AND close_reason IS NULL)),
    CONSTRAINT issues_merged_only_for_pr CHECK (close_reason IS NULL OR close_reason <> 'merged' OR kind = 'pull_request'),
    CONSTRAINT issues_milestone_fk FOREIGN KEY (milestone_id, repo_id)
        REFERENCES hosting.milestones (id, repo_id)
);
CREATE INDEX issues_author_idx ON hosting.issues (author_id);
CREATE INDEX issues_closed_by_idx ON hosting.issues (closed_by_id) WHERE closed_by_id IS NOT NULL;
CREATE INDEX issues_milestone_idx ON hosting.issues (milestone_id) WHERE milestone_id IS NOT NULL;

CREATE INDEX issues_open_list_idx ON hosting.issues (repo_id, created_at DESC) INCLUDE (number, title, kind)
    WHERE state = 'open';
GO

CREATE TABLE hosting.issue_assignees (
    issue_id bigint NOT NULL CONSTRAINT issue_assignees_issue_fk REFERENCES hosting.issues (id) ON DELETE CASCADE,
    user_id bigint NOT NULL CONSTRAINT issue_assignees_user_fk REFERENCES hosting.users (id) ON DELETE CASCADE,
    assigned_by_id bigint NULL CONSTRAINT issue_assignees_assigned_by_fk REFERENCES hosting.users (id),
    assigned_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT issue_assignees_pkey PRIMARY KEY (issue_id, user_id)
);
CREATE INDEX issue_assignees_user_idx ON hosting.issue_assignees (user_id);
CREATE INDEX issue_assignees_assigned_by_idx ON hosting.issue_assignees (assigned_by_id) WHERE assigned_by_id IS NOT NULL;
GO

CREATE TABLE hosting.issue_labels (
    issue_id bigint NOT NULL,
    label_id bigint NOT NULL,
    repo_id bigint NOT NULL,
    added_by_id bigint NULL CONSTRAINT issue_labels_added_by_fk REFERENCES hosting.users (id) ON DELETE SET NULL,
    added_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT issue_labels_pkey PRIMARY KEY (issue_id, label_id),
    CONSTRAINT issue_labels_issue_fk FOREIGN KEY (issue_id, repo_id)
        REFERENCES hosting.issues (id, repo_id) ON DELETE CASCADE,
    CONSTRAINT issue_labels_label_fk FOREIGN KEY (label_id, repo_id)
        REFERENCES hosting.labels (id, repo_id)
);
CREATE INDEX issue_labels_label_idx ON hosting.issue_labels (label_id);
CREATE INDEX issue_labels_added_by_idx ON hosting.issue_labels (added_by_id) WHERE added_by_id IS NOT NULL;
GO

CREATE TABLE hosting.issue_comments (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT issue_comments_pkey PRIMARY KEY,
    issue_id bigint NOT NULL CONSTRAINT issue_comments_issue_fk REFERENCES hosting.issues (id) ON DELETE CASCADE,
    author_id bigint NOT NULL CONSTRAINT issue_comments_author_fk REFERENCES hosting.users (id),
    body nvarchar(max) NOT NULL CONSTRAINT issue_comments_body_ok CHECK (LEN(body) >= 1),
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    edited_at datetime2(3) NULL
);
CREATE INDEX issue_comments_issue_idx ON hosting.issue_comments (issue_id, created_at);
CREATE INDEX issue_comments_author_idx ON hosting.issue_comments (author_id);
GO

CREATE TABLE hosting.pull_requests (
    issue_id bigint NOT NULL CONSTRAINT pull_requests_pkey PRIMARY KEY,
    issue_kind varchar(12) NOT NULL DEFAULT 'pull_request' CONSTRAINT pull_requests_kind_is_pr CHECK (issue_kind = 'pull_request'),
    base_repo_id bigint NOT NULL,
    network_id bigint NOT NULL,
    base_ref_name varchar(255) COLLATE Latin1_General_100_BIN2 NOT NULL,
    head_repo_id bigint NULL,
    head_ref_name varchar(255) COLLATE Latin1_General_100_BIN2 NOT NULL,
    head_commit_id bigint NOT NULL,
    is_draft bit NOT NULL DEFAULT 0,
    merged_at datetime2(3) NULL,
    merged_by_id bigint NULL CONSTRAINT pull_requests_merged_by_fk REFERENCES hosting.users (id),
    merge_commit_id bigint NULL,
    merge_method varchar(6) NULL,
    CONSTRAINT pull_requests_issue_network_key UNIQUE (issue_id, network_id),
    CONSTRAINT pull_requests_issue_repo_key UNIQUE (issue_id, base_repo_id),
    CONSTRAINT pull_requests_base_ref_valid CHECK (hosting.is_valid_ref_name(base_ref_name) = 1),
    CONSTRAINT pull_requests_head_ref_valid CHECK (hosting.is_valid_ref_name(head_ref_name) = 1),
    CONSTRAINT pull_requests_merge_method_ok CHECK (merge_method IN ('merge', 'squash', 'rebase')),
    CONSTRAINT pull_requests_merge_fields CHECK (
           (merged_at IS NULL AND merged_by_id IS NULL AND merge_commit_id IS NULL AND merge_method IS NULL)
        OR (merged_at IS NOT NULL AND merged_by_id IS NOT NULL AND merge_commit_id IS NOT NULL AND merge_method IS NOT NULL)),
    CONSTRAINT pull_requests_draft_not_merged CHECK (NOT (is_draft = 1 AND merged_at IS NOT NULL)),
    CONSTRAINT pull_requests_head_differs CHECK (head_repo_id IS NULL OR head_repo_id <> base_repo_id OR head_ref_name <> base_ref_name),
    CONSTRAINT pull_requests_issue_fk FOREIGN KEY (issue_id, base_repo_id, issue_kind)
        REFERENCES hosting.issues (id, repo_id, kind) ON DELETE CASCADE,
    CONSTRAINT pull_requests_base_repo_fk FOREIGN KEY (base_repo_id, network_id)
        REFERENCES hosting.repositories (id, network_id),
    CONSTRAINT pull_requests_head_repo_fk FOREIGN KEY (head_repo_id, network_id)
        REFERENCES hosting.repositories (id, network_id),
    CONSTRAINT pull_requests_head_commit_fk FOREIGN KEY (head_commit_id, network_id)
        REFERENCES hosting.commits (id, network_id),
    CONSTRAINT pull_requests_merge_commit_fk FOREIGN KEY (merge_commit_id, network_id)
        REFERENCES hosting.commits (id, network_id)
);
CREATE INDEX pull_requests_base_idx ON hosting.pull_requests (base_repo_id, base_ref_name);
CREATE INDEX pull_requests_head_idx ON hosting.pull_requests (head_repo_id, head_ref_name);
CREATE INDEX pull_requests_head_commit_idx ON hosting.pull_requests (head_commit_id);
CREATE INDEX pull_requests_merge_commit_idx ON hosting.pull_requests (merge_commit_id) WHERE merge_commit_id IS NOT NULL;
CREATE INDEX pull_requests_merged_by_idx ON hosting.pull_requests (merged_by_id) WHERE merged_by_id IS NOT NULL;
GO

CREATE TABLE hosting.pull_request_head_updates (
    pr_id bigint NOT NULL,
    seq int NULL,
    network_id bigint NOT NULL,
    commit_id bigint NOT NULL,
    push_id bigint NULL CONSTRAINT pr_head_updates_push_fk REFERENCES hosting.pushes (id),
    updated_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT pr_head_updates_seq_ok CHECK (seq IS NOT NULL AND seq >= 1),
    CONSTRAINT pr_head_updates_pr_fk FOREIGN KEY (pr_id, network_id)
        REFERENCES hosting.pull_requests (issue_id, network_id) ON DELETE CASCADE,
    CONSTRAINT pr_head_updates_commit_fk FOREIGN KEY (commit_id, network_id)
        REFERENCES hosting.commits (id, network_id)
);

CREATE UNIQUE CLUSTERED INDEX pr_head_updates_pkey ON hosting.pull_request_head_updates (pr_id, seq);
CREATE INDEX pr_head_updates_commit_idx ON hosting.pull_request_head_updates (commit_id);
CREATE INDEX pr_head_updates_push_idx ON hosting.pull_request_head_updates (push_id) WHERE push_id IS NOT NULL;
GO

CREATE TABLE hosting.pull_request_reviews (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT pull_request_reviews_pkey PRIMARY KEY,
    pr_id bigint NOT NULL,
    network_id bigint NOT NULL,
    reviewer_id bigint NOT NULL CONSTRAINT pull_request_reviews_reviewer_fk REFERENCES hosting.users (id),
    commit_id bigint NOT NULL,
    state varchar(20) NOT NULL,
    body nvarchar(max) NOT NULL DEFAULT N'',
    submitted_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    dismissed_at datetime2(3) NULL,
    CONSTRAINT pull_request_reviews_id_pr_key UNIQUE (id, pr_id),
    CONSTRAINT pull_request_reviews_state_ok CHECK (state IN ('commented', 'approved', 'changes_requested', 'dismissed')),
    CONSTRAINT pull_request_reviews_dismissed CHECK (
           (state = 'dismissed' AND dismissed_at IS NOT NULL) OR (state <> 'dismissed' AND dismissed_at IS NULL)),
    CONSTRAINT pull_request_reviews_pr_fk FOREIGN KEY (pr_id, network_id)
        REFERENCES hosting.pull_requests (issue_id, network_id) ON DELETE CASCADE,
    CONSTRAINT pull_request_reviews_commit_fk FOREIGN KEY (commit_id, network_id)
        REFERENCES hosting.commits (id, network_id)
);

CREATE INDEX pull_request_reviews_gate_idx ON hosting.pull_request_reviews (pr_id, reviewer_id, submitted_at DESC, id DESC)
    INCLUDE (state, commit_id);
CREATE INDEX pull_request_reviews_reviewer_idx ON hosting.pull_request_reviews (reviewer_id);
CREATE INDEX pull_request_reviews_commit_idx ON hosting.pull_request_reviews (commit_id);
GO

CREATE TABLE hosting.review_comments (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT review_comments_pkey PRIMARY KEY,
    review_id bigint NOT NULL,
    pr_id bigint NOT NULL,
    author_id bigint NOT NULL CONSTRAINT review_comments_author_fk REFERENCES hosting.users (id),
    path nvarchar(800) NULL,
    line int NULL CONSTRAINT review_comments_line_ok CHECK (line >= 1),
    body nvarchar(max) NOT NULL CONSTRAINT review_comments_body_ok CHECK (LEN(body) >= 1),
    in_reply_to_id bigint NULL,
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT review_comments_id_pr_key UNIQUE (id, pr_id),
    CONSTRAINT review_comments_position CHECK (
           ((in_reply_to_id IS NULL AND path IS NOT NULL) OR (in_reply_to_id IS NOT NULL AND path IS NULL))
       AND ((path IS NULL AND line IS NULL) OR (path IS NOT NULL AND line IS NOT NULL))),
    CONSTRAINT review_comments_review_fk FOREIGN KEY (review_id, pr_id)
        REFERENCES hosting.pull_request_reviews (id, pr_id) ON DELETE CASCADE,
    CONSTRAINT review_comments_reply_fk FOREIGN KEY (in_reply_to_id, pr_id)
        REFERENCES hosting.review_comments (id, pr_id)
);
CREATE INDEX review_comments_review_idx ON hosting.review_comments (review_id);
CREATE INDEX review_comments_pr_idx ON hosting.review_comments (pr_id, created_at);
CREATE INDEX review_comments_reply_idx ON hosting.review_comments (in_reply_to_id) WHERE in_reply_to_id IS NOT NULL;
CREATE INDEX review_comments_author_idx ON hosting.review_comments (author_id);
GO

CREATE TABLE hosting.review_requests (
    id bigint IDENTITY(1,1) NOT NULL CONSTRAINT review_requests_pkey PRIMARY KEY,
    pr_id bigint NOT NULL CONSTRAINT review_requests_pr_fk REFERENCES hosting.pull_requests (issue_id) ON DELETE CASCADE,
    requested_user_id bigint NULL CONSTRAINT review_requests_user_fk REFERENCES hosting.users (id),
    requested_team_id bigint NULL CONSTRAINT review_requests_team_fk REFERENCES hosting.teams (id) ON DELETE CASCADE,
    requested_by_id bigint NULL CONSTRAINT review_requests_by_fk REFERENCES hosting.users (id),
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT review_requests_one_target CHECK (
           (requested_user_id IS NOT NULL AND requested_team_id IS NULL)
        OR (requested_user_id IS NULL AND requested_team_id IS NOT NULL)),
    CONSTRAINT review_requests_unique UNIQUE (pr_id, requested_user_id, requested_team_id)
);
CREATE INDEX review_requests_user_idx ON hosting.review_requests (requested_user_id) WHERE requested_user_id IS NOT NULL;
CREATE INDEX review_requests_team_idx ON hosting.review_requests (requested_team_id) WHERE requested_team_id IS NOT NULL;
CREATE INDEX review_requests_by_idx ON hosting.review_requests (requested_by_id) WHERE requested_by_id IS NOT NULL;
GO

DECLARE @first date = DATEADD(month, -24, DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1));
DECLARE @list nvarchar(max) = N'';
DECLARE @i int = 0;
WHILE @i <= 27
BEGIN
    SET @list += CASE WHEN @i > 0 THEN N', ' ELSE N'' END
               + N'''' + CONVERT(nchar(10), DATEADD(month, @i, @first), 23) + N'''';
    SET @i += 1;
END;

EXEC (N'CREATE PARTITION FUNCTION pf_issue_events_month (datetime2(3)) AS RANGE RIGHT FOR VALUES (' + @list + N');');
GO
CREATE PARTITION SCHEME ps_issue_events_month AS PARTITION pf_issue_events_month ALL TO ([PRIMARY]);
GO

CREATE TABLE hosting.issue_events (
    id bigint IDENTITY(1,1) NOT NULL,
    issue_id bigint NOT NULL,
    repo_id bigint NOT NULL,
    actor_id bigint NULL CONSTRAINT issue_events_actor_fk REFERENCES hosting.users (id),
    event_type varchar(20) NOT NULL,
    payload nvarchar(max) NOT NULL DEFAULT N'{}',
    created_at datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME(),
    CONSTRAINT issue_events_pkey PRIMARY KEY CLUSTERED (id, created_at) ON ps_issue_events_month (created_at),
    CONSTRAINT issue_events_type_ok CHECK (event_type IN (
        'opened', 'closed', 'reopened', 'renamed', 'labeled', 'unlabeled', 'assigned', 'unassigned',
        'milestoned', 'demilestoned', 'review_requested', 'review_submitted', 'review_dismissed',
        'head_updated', 'merged', 'converted_to_draft', 'ready_for_review')),
    CONSTRAINT issue_events_payload_is_object CHECK (ISJSON(payload, OBJECT) = 1),
    CONSTRAINT issue_events_issue_fk FOREIGN KEY (issue_id, repo_id)
        REFERENCES hosting.issues (id, repo_id) ON DELETE CASCADE
) ON ps_issue_events_month (created_at);
CREATE INDEX issue_events_issue_idx ON hosting.issue_events (issue_id, created_at) ON ps_issue_events_month (created_at);
CREATE INDEX issue_events_actor_idx ON hosting.issue_events (actor_id) WHERE actor_id IS NOT NULL ON ps_issue_events_month (created_at);
GO
