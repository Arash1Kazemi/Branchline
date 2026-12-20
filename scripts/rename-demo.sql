-- Upgrade only the original fictional profiles. Preserve commit and event history.
SET XACT_ABORT ON;
IF DB_NAME() <> N'BranchlineDemo' THROW 51000, 'Expected the demo database', 1;
IF NOT EXISTS (SELECT 1 FROM hosting.accounts WHERE login=N'acme') RETURN;

DECLARE @names TABLE (old_login nvarchar(39) PRIMARY KEY, new_login nvarchar(39),
                      old_name nvarchar(255), new_name nvarchar(255));
INSERT @names VALUES
    ('alice','sara','Alice Anders','Sara Ahmadi'),
    ('bob','kian','Bob Brown','Kian Moradi'),
    ('carol','nika','Carol Chen','Nika Hosseini'),
    ('dave','reza','Dave Diaz','Reza Karimi'),
    ('erin','mina','Erin Evans','Mina Rahimi'),
    ('frank','omid','Frank Fox','Omid Azadi'),
    ('heidi','shirin','Heidi Hill','Shirin Farhadi'),
    ('acme','pars','ACME Rockets Ltd.','Pars Rockets Ltd.');

BEGIN TRANSACTION;
IF (SELECT COUNT(*) FROM @names n
    JOIN hosting.accounts a ON a.login=n.old_login
    LEFT JOIN hosting.users u ON u.id=a.id
    LEFT JOIN hosting.organizations o ON o.id=a.id
    WHERE COALESCE(u.display_name,o.display_name)=n.old_name) <> 8
    THROW 51001, 'Unexpected demo accounts. No profiles changed.', 1;

UPDATE u SET display_name=n.new_name
FROM hosting.users u JOIN hosting.accounts a ON a.id=u.id JOIN @names n ON n.old_login=a.login;
UPDATE o SET display_name=n.new_name
FROM hosting.organizations o JOIN hosting.accounts a ON a.id=o.id JOIN @names n ON n.old_login=a.login;
UPDATE e SET email=REPLACE(REPLACE(e.email,n.old_login,n.new_login),'@acme.test','@pars.test')
FROM hosting.user_emails e JOIN hosting.accounts a ON a.id=e.user_id JOIN @names n ON n.old_login=a.login;
UPDATE r SET description=N'Kian''s fork of pars/rocket.'
FROM hosting.repositories r JOIN hosting.accounts a ON a.id=r.owner_id
WHERE a.login=N'bob' AND r.name=N'rocket' AND r.description=N'Bob''s fork of acme/rocket.';
UPDATE a SET login=n.new_login FROM hosting.accounts a JOIN @names n ON n.old_login=a.login;
COMMIT;
