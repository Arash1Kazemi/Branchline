USE GitHosting;
GO
CREATE OR ALTER VIEW hosting.repository_list
AS
SELECT r.id, a.login AS owner, r.name, r.visibility, r.default_branch, r.star_count,
       pa.login + N'/' + p.name AS fork_of
FROM hosting.repositories r
JOIN hosting.accounts a ON a.id = r.owner_id
LEFT JOIN hosting.repositories p ON p.id = r.parent_repo_id
LEFT JOIN hosting.accounts pa ON pa.id = p.owner_id;
GO

CREATE OR ALTER VIEW hosting.open_pull_requests
AS
SELECT i.repo_id, i.number, i.title, a.login AS author,
       pr.head_ref_name, pr.base_ref_name, pr.is_draft,
       (SELECT COUNT(DISTINCT v.reviewer_id)
        FROM hosting.pull_request_reviews v
        WHERE v.pr_id = pr.issue_id
          AND v.commit_id = pr.head_commit_id
          AND v.state = 'approved') AS approvals
FROM hosting.pull_requests pr
JOIN hosting.issues i ON i.id = pr.issue_id
JOIN hosting.accounts a ON a.id = i.author_id
WHERE i.state = 'open';
GO
