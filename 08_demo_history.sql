USE GitHosting;
GO
-- Extend only the isolated teaching dataset. Keep Bob's original pull request open.
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DECLARE @repo bigint, @net bigint, @alice bigint, @carol bigint, @dave bigint;
SELECT @repo=r.id, @net=r.network_id FROM hosting.repositories r
JOIN hosting.accounts a ON a.id=r.owner_id WHERE a.login='acme' AND r.name='rocket';
SELECT @alice=id FROM hosting.accounts WHERE login='alice';
SELECT @dave=id FROM hosting.accounts WHERE login='dave';
SELECT @carol=id FROM hosting.accounts WHERE login='carol';
EXEC sys.sp_set_session_context N'user_id', @alice;
DECLARE @base bigint=(SELECT commit_id FROM hosting.refs WHERE repo_id=@repo AND name='main'),
        @prev bigint, @id bigint, @sha char(40), @parents varchar(90), @time datetime2(3);
IF NOT EXISTS (SELECT 1 FROM hosting.commits WHERE id=@base AND sha=hosting.sha_of('c10'))
    THROW 50004, 'Expected original demo branch', 1;
DECLARE @history TABLE (n int PRIMARY KEY, label varchar(5), parent varchar(5), second_parent varchar(5),
    actor bigint, hours_ago int, msg nvarchar(120), branch varchar(40), cid bigint);
INSERT @history VALUES
 (1,'c16','c10',NULL,@alice,180,'Extract simulation parameters','main',NULL),
 (2,'c17','c16',NULL,@carol,145,'Add telemetry event buffer',NULL,NULL),
 (3,'c18','c16',NULL,@dave,122,'Validate engine inputs',NULL,NULL),
 (4,'c19','c17',NULL,@carol,96,'Stream telemetry samples',NULL,NULL),
 (5,'c20','c18',NULL,@dave,72,'Handle zero thrust at startup','fix/thrust',NULL),
 (6,'c21','c16',NULL,@alice,49,'Document launch parameters','main',NULL),
 (7,'c22','c19',NULL,@carol,32,'Add telemetry integration tests','feature/telemetry',NULL),
 (8,'c23','c21','c22',@alice,16,'Merge telemetry into main','main',NULL),
 (9,'c24','c23',NULL,@alice,2,'Improve engine startup checks','main',NULL);
DECLARE @n int=1, @actor bigint, @branch varchar(40), @msg nvarchar(120), @author nvarchar(100), @email nvarchar(200);
WHILE @n<=9
BEGIN
    SELECT @sha=hosting.sha_of(h.label),
        @parents=CONCAT(hosting.sha_of(h.parent),CASE WHEN h.second_parent IS NOT NULL THEN ','+hosting.sha_of(h.second_parent) END),
        @time=DATEADD(hour,-h.hours_ago,SYSUTCDATETIME()), @actor=h.actor, @branch=h.branch,
        @msg=h.msg, @author=u.display_name, @email=e.email
    FROM @history h JOIN hosting.users u ON u.id=h.actor
    JOIN hosting.user_emails e ON e.user_id=u.id AND e.is_primary=1 WHERE n=@n;
    EXEC hosting.add_commit @net,@sha,@parents,@author,@email,@time,@msg,NULL,NULL,NULL,@id OUTPUT;
    UPDATE @history SET cid=@id WHERE n=@n;
    IF @branch IS NOT NULL
    BEGIN
        SET @prev=(SELECT commit_id FROM hosting.refs WHERE repo_id=@repo AND name=@branch);
        INSERT hosting.pushes (repo_id,network_id,pusher_id,ref_kind,ref_name,old_commit_id,new_commit_id,pushed_at)
        VALUES (@repo,@net,@actor,'branch',@branch,@prev,@id,@time);
        IF @prev IS NULL
            INSERT hosting.refs (repo_id,network_id,kind,name,commit_id,created_at,updated_at)
            VALUES (@repo,@net,'branch',@branch,@id,@time,@time);
        ELSE
            UPDATE hosting.refs SET updated_at=@time, commit_id=@id
            WHERE repo_id=@repo AND name=@branch;
    END;
    SET @n+=1;
END;
INSERT hosting.paths(network_id,path) VALUES (@net,'src/telemetry.c'),(@net,'tests/test_telemetry.py');
INSERT hosting.file_changes (network_id,commit_id,path_id,change_type,additions,deletions)
SELECT @net,h.cid,p.id,f.kind,f.plus,f.minus
FROM (VALUES (1,'src/engine.c','modified',18,12),(2,'src/telemetry.c','added',60,0),
 (3,'src/engine.c','modified',37,12),(4,'src/telemetry.c','modified',35,6),
 (5,'src/thrust.c','modified',14,7),(6,'docs/guide.md','modified',9,0),
 (7,'tests/test_telemetry.py','added',64,0),(9,'src/engine.c','modified',28,7),
 (9,'src/thrust.c','modified',12,4),(9,'tests/test_core.py','modified',42,1),
 (9,'docs/guide.md','modified',4,0)) f(n,path,kind,plus,minus)
JOIN @history h ON h.n=f.n JOIN hosting.paths p ON p.network_id=@net AND p.path=f.path;
EXEC sys.sp_set_session_context N'user_id', NULL;
COMMIT;
GO
