USE BranchlineDemo;
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @pr bigint=(SELECT issue_id FROM hosting.pull_requests WHERE head_ref_name='feature/login'),
        @alice bigint=(SELECT id FROM hosting.accounts WHERE login='alice'),
        @dave bigint=(SELECT id FROM hosting.accounts WHERE login='dave'),
        @carol bigint=(SELECT id FROM hosting.accounts WHERE login='carol'),
        @head bigint, @base bigint, @net bigint, @merged bigint;
SELECT @head=p.head_commit_id, @base=r.commit_id, @net=p.network_id
FROM hosting.pull_requests p JOIN hosting.refs r ON r.repo_id=p.base_repo_id AND r.name=p.base_ref_name
WHERE p.issue_id=@pr;
IF @head IS NULL OR @base IS NULL THROW 51000, 'Missing seed pull request', 1;
EXECUTE AS USER = 'branchline_reader';
IF ISNULL(HAS_PERMS_BY_NAME('hosting.issues','OBJECT','SELECT'),0)=1
   OR ISNULL(HAS_PERMS_BY_NAME('hosting.merge_pull_request','OBJECT','EXECUTE'),0)=1
   OR ISNULL(HAS_PERMS_BY_NAME('hosting.explore','OBJECT','EXECUTE'),0)=0
    THROW 51000,'Unexpected reader permissions',1;
REVERT;
EXEC sys.sp_set_session_context N'user_id', @alice;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC hosting.merge_pull_request @pr,'merge',@head,@base,@merged OUTPUT;
    THROW 51000,'A stale review allowed the merge',1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT>0 ROLLBACK;
    IF ERROR_NUMBER()<>50004 OR ERROR_MESSAGE() NOT LIKE '%latest commit needs approval%' THROW;
END CATCH;
BEGIN TRANSACTION;
INSERT hosting.pull_request_reviews(pr_id,network_id,reviewer_id,commit_id,state)
VALUES (@pr,@net,@carol,@head,'approved'),(@pr,@net,@dave,@head,'changes_requested');
IF NOT EXISTS(SELECT 1 FROM hosting.merge_gate_problems(@pr,@alice,0) WHERE problem LIKE '%requested changes%')
    THROW 51000,'Changes request did not block',1;
INSERT hosting.pull_request_reviews(pr_id,network_id,reviewer_id,commit_id,state)
VALUES (@pr,@net,@dave,@head,'approved'),(@pr,@net,@dave,@head,'commented');
IF EXISTS(SELECT 1 FROM hosting.merge_gate_problems(@pr,@alice,0))
    THROW 51000,'Latest approval did not replace previous decision',1;
EXEC hosting.merge_pull_request @pr,'merge',@head,@base,@merged OUTPUT;
IF NOT EXISTS(SELECT 1 FROM hosting.issues WHERE id=@pr AND close_reason='merged')
   OR (SELECT COUNT(*) FROM hosting.commit_parents WHERE commit_id=@merged AND parent_id IN (@head,@base))<>2
   OR NOT EXISTS(SELECT 1 FROM hosting.issue_events WHERE issue_id=@pr AND event_type='merged')
    THROW 51000,'Incomplete merge',1;
ROLLBACK;
IF NOT EXISTS(SELECT 1 FROM hosting.issues WHERE id=@pr AND state='open')
    THROW 51000,'Merge rollback failed',1;
PRINT 'PASS reader grants, stale head, change request, fresh approval, merge and rollback';
GO
