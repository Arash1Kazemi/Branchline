USE GitHosting;
GO
-- A preview may replace one reviewer's decision. The real gate always passes NULL.
CREATE OR ALTER FUNCTION hosting.evaluate_merge (
    @pr_id bigint, @merger_id bigint, @after_merge bit, @preview_approval bigint
)
RETURNS @problems TABLE (problem nvarchar(500) NOT NULL)
AS
BEGIN
    DECLARE @state varchar(6), @author bigint, @merged datetime2(3), @draft bit,
            @repo bigint, @head bigint;
    SELECT @state=i.state, @author=i.author_id, @merged=p.merged_at, @draft=p.is_draft,
           @repo=p.base_repo_id, @head=p.head_commit_id
    FROM hosting.pull_requests p JOIN hosting.issues i ON i.id=p.issue_id
    WHERE p.issue_id=@pr_id;
    IF @@ROWCOUNT=0
    BEGIN
        INSERT @problems VALUES (N'the pull request does not exist');
        RETURN;
    END;
    IF @merged IS NOT NULL AND @after_merge=0
        INSERT @problems VALUES (N'the pull request is already merged');
    ELSE IF @state <> 'open'
        INSERT @problems VALUES (N'the pull request is closed');
    IF @draft=1 INSERT @problems VALUES (N'the pull request is a draft');
    IF ISNULL(hosting.effective_level(@merger_id, @repo),0)<3
        INSERT @problems VALUES (N'the merger needs write permission on the base repository');

    DECLARE @approved int, @blocked int;
    ;WITH ranked AS (
        SELECT reviewer_id, state, ROW_NUMBER() OVER (
            PARTITION BY reviewer_id ORDER BY submitted_at DESC, id DESC
        ) AS rn
        FROM hosting.pull_request_reviews
        WHERE pr_id=@pr_id AND commit_id=@head AND state IN ('approved','changes_requested')
          AND (@preview_approval IS NULL OR reviewer_id<>@preview_approval)
    ), decisions AS (
        SELECT reviewer_id, state FROM ranked WHERE rn=1
        UNION ALL SELECT @preview_approval, 'approved' WHERE @preview_approval IS NOT NULL
    )
    SELECT @approved=COUNT(CASE WHEN state='approved' THEN 1 END),
           @blocked=COUNT(CASE WHEN state='changes_requested' THEN 1 END)
    FROM decisions WHERE reviewer_id<>@author AND hosting.effective_level(reviewer_id,@repo)>=3;
    IF @approved=0 INSERT @problems VALUES (N'the latest commit needs approval from a non-author with write access');
    IF @blocked>0 INSERT @problems VALUES (N'a reviewer has requested changes on the latest commit');
    RETURN;
END;
GO
ALTER FUNCTION hosting.merge_gate_problems (@pr_id bigint, @merger_id bigint, @after_merge bit)
RETURNS @problems TABLE (problem nvarchar(500) NOT NULL)
AS
BEGIN
    INSERT @problems SELECT problem FROM hosting.evaluate_merge(@pr_id,@merger_id,@after_merge,NULL);
    RETURN;
END;
GO
