'use client';
import { useState } from 'react';
import {
  BookOpen,
  BookMarked,
  CircleDot,
  Database,
  GitBranch,
  GitFork,
  GitGraph,
  GitPullRequest,
  LockKeyhole,
  Users,
  ShieldCheck,
  ShieldAlert,
  MessageSquare,
  ArrowRightLeft,
  ArrowLeft,
  ChevronRight,
  CircleCheck,
} from 'lucide-react';
import { useApi, ago, short, lanes, type Snapshot, type Issue, type Person } from './data';
import { Graph, Compare } from './graph';
import { Avatar, Choice, Modal, Pill } from './widgets';

const tabs = ['Commit graph', 'Branches', 'Issues', 'Pull requests', 'Access'];
const icons = [GitGraph, GitBranch, CircleDot, GitPullRequest, Users];
export default function Home() {
  const [repo, setRepo] = useState(1);
  const [tab, setTab] = useState(0);
  const [modal, setModal] = useState('');
  const [branch, setBranch] = useState('');
  const [retry, setRetry] = useState(0);
  const { data, failed } = useApi<Snapshot>('/api/repos/' + repo + '?refresh=' + retry);
  const current = data?.repos.find((r) => r.id === repo);
  const branches = data?.refs.filter((r) => r.kind === 'branch') || [];
  const items = data?.issues.filter((i) => i.kind === (tab === 2 ? 'issue' : 'pull_request')) || [];
  function go(index: number, name = '') {
    setTab(index);
    setBranch(name);
    setModal('');
    window.scrollTo(0, 0);
  }
  function changeRepo(id: string) {
    setRepo(Number(id));
    go(0);
  }
  return (
    <>
      <header className="top">
        <div className="wrap">
          <button className="brand" onClick={() => changeRepo('1')}>
            <img src="/icon.svg" width={34} height={34} alt="" />
            Branchline
          </button>
          {current && data && (
            <Choice
              label="Repository"
              value={String(repo)}
              change={changeRepo}
              options={data.repos.map((r) => ({ value: String(r.id), label: r.owner + '/' + r.name }))}
            >
              <BookMarked size={17} />
              {current.owner}
              <span>/</span>
              <b>{current.name}</b>
              {current.visibility === 'private' && <LockKeyhole size={13} />}
            </Choice>
          )}
          <span className={'status ' + (data ? 'live' : '')}>
            <i />
            SQL Server
          </span>
          <button className="guide" aria-label="Project guide" onClick={() => setModal('guide')}>
            <BookOpen />
            <span>Project guide</span>
          </button>
        </div>
      </header>
      {data && current ? (
        <>
          <nav>
            <div className="wrap">
              {tabs.map((name, i) => {
                const Icon = icons[i];
                const count =
                  i === 2 || i === 3
                    ? data.issues.filter((t) => t.kind === (i === 2 ? 'issue' : 'pull_request')).length
                    : 0;
                return (
                  <button
                    aria-label={name}
                    aria-current={tab === i ? 'page' : undefined}
                    key={name}
                    onClick={() => go(i)}
                  >
                    <Icon />
                    <span>{name}</span>
                    <span className="compact">
                      {['Graph', 'Branches', 'Issues', 'Pulls', 'Access'][i]}
                    </span>
                    {count > 0 && <small>{count}</small>}
                  </button>
                );
              })}
            </div>
          </nav>
          <main className="wrap" key={repo}>
            {tab !== 0 && (
              <div className="heading">
                <div>
                  <h1>{tabs[tab]}</h1>
                  <p>
                    {current.owner}/{current.name} · {current.description}
                  </p>
                </div>
                {tab === 1 && branches.length > 1 && (
                  <button className="primary" onClick={() => setModal('compare')}>
                    <ArrowRightLeft />
                    Compare
                  </button>
                )}
              </div>
            )}
            {tab === 0 && (
              <Graph
                commits={data.commits}
                refs={data.refs}
                branch={branch}
                choose={setBranch}
                compare={() => setModal('compare')}
              />
            )}
            {tab === 1 && (
              <div className="card">
                {branches.map((b) => {
                  const c = data.commits.find((c) => c.sha === b.sha)!;
                  return (
                    <button key={b.name} className="list" onClick={() => go(0, b.name)}>
                      <div>
                        <Pill item={b} lane={lanes(data.commits, branches.slice(0, 1)).get(c.sha)!} />
                        {b.name === current.defaultBranch && <small>Default</small>}
                        <p>{c.message}</p>
                      </div>
                      <code>{short(c.sha)}</code>
                      <ChevronRight />
                    </button>
                  );
                })}
              </div>
            )}
            {(tab === 2 || tab === 3) && (
              <Tickets
                key={tab}
                repo={repo}
                items={items}
                people={data.people}
                openBranch={(id, name) => {
                  setRepo(id);
                  go(0, name);
                }}
              />
            )}
            {tab === 4 && (
              <div className="card">
                <header className="section">
                  <h2>
                    <ShieldCheck />
                    Effective permissions
                  </h2>
                  <code>hosting.effective_level</code>
                </header>
                <p className="explain">
                  SQL Server takes the highest permission granted by ownership, organization membership,
                  team inheritance, direct access or public visibility.
                </p>
                {data.people.map((p) => (
                  <div key={p.login} className="list">
                    <Avatar name={p.login} />
                    <div>
                      <b>{p.name}</b>
                      <p>
                        {[
                          p.ownsRepo ? 'Repository owner' : null,
                          p.orgRole && 'Organization ' + p.orgRole,
                          p.directGrant && 'Direct grant (' + p.directGrant + ')',
                          ...p.teams.map(
                            (t) =>
                              (t.inherited ? 'Inherited from ' : '') +
                              t.name +
                              ' (' +
                              t.permission +
                              ')',
                          ),
                          current.visibility === 'public' ? 'Public read' : null,
                        ]
                          .filter(Boolean)
                          .join(' · ') || 'No applicable grants'}
                      </p>
                    </div>
                    <span className="badge">{p.permission}</span>
                  </div>
                ))}
              </div>
            )}
            <footer>
              <span>
                <Database />
                SQL Server · Demo data
              </span>
              <button className="link" onClick={() => setModal('guide')}>
                How this works <ChevronRight />
              </button>
            </footer>
          </main>
        </>
      ) : (
        <main className="wrap">
          <div className="card empty" role="status">
            {failed ? (
              <>
                <p>Couldn’t load the repository.</p>
                <button className="primary" onClick={() => setRetry(retry + 1)}>
                  Retry
                </button>
              </>
            ) : (
              'Loading repository…'
            )}
          </div>
        </main>
      )}
      {modal === 'compare' && branches.length > 1 && (
        <Compare repo={repo} branches={branches} close={() => setModal('')} open={(b) => go(0, b)} />
      )}
      {modal === 'guide' && (
        <Modal title="Project guide" close={() => setModal('')}>
          <h3>How does a code host decide what can merge?</h3>
          <p>
            Branchline is an interactive SQL Server project. Next.js displays repository history and
            NestJS calls stored procedures in a separate sample database. Every identity and repository
            here is fictional, including private forks.
          </p>
          <h3>
            <GitFork />
            Follow the history
          </h3>
          <p>
            Each dot represents a commit. Follow a line to its parent, select a merge to see both
            parents, or compare two branches to find their shared ancestor.
          </p>
          <h3>
            <GitPullRequest />
            Try the merge rules
          </h3>
          <p>
            Kian pushed another commit after Nika’s approval. Open pull request #3 and preview a fresh
            approval from Reza. Then change the merger to Mina to see why permissions matter.
          </p>
          <p>
            This demo is read-only. You can try different choices without changing anyone else’s view.
          </p>
          <button
            className="primary"
            onClick={() => {
              setRepo(1);
              go(3);
            }}
          >
            Explore pull request #3 <ChevronRight />
          </button>
        </Modal>
      )}
    </>
  );
}

function Tickets({
  repo,
  items,
  people,
  openBranch,
}: {
  repo: number;
  items: Issue[];
  people: Person[];
  openBranch: (id: number, name: string) => void;
}) {
  const [id, setId] = useState(items[0]?.number);
  const issue = items.find((i) => i.number === id);
  if (!issue) return <div className="card empty">No entries in this repository.</div>;
  const pull = issue.kind === 'pull_request';
  return (
    <div className="workspace tickets">
      <div className="card">
        {items.map((i) => {
          const Icon = pull ? GitPullRequest : i.state === 'open' ? CircleDot : CircleCheck;
          return (
            <button
              className={'list ' + (issue === i ? 'selected' : '')}
              key={i.number}
              onClick={() => setId(i.number)}
            >
              <Icon className={i.state} />
              <div>
                <b>{i.title}</b>
                <p>
                  #{i.number} · {i.author} · {i.state}
                </p>
              </div>
              <ChevronRight />
            </button>
          );
        })}
      </div>
      <div className="card">
        <article>
          <h2>
            {issue.title} <span>#{issue.number}</span>
          </h2>
          <p>{issue.body}</p>
          {issue.labels.map((l) => (
            <small key={l.name}>{l.name}</small>
          ))}
          {issue.milestone && <small>{issue.milestone}</small>}
          {issue.reason && <p>Closed · {issue.reason.replaceAll('_', ' ')}</p>}
          {pull && (
            <p className="flow">
              <code>{issue.base}</code>
              <ArrowLeft size={16} />
              <button className="link" onClick={() => openBranch(issue.source!, issue.head!)}>
                {issue.head} · {short(issue.headSha!)}
              </button>
            </p>
          )}
        </article>
        {pull && <Preview repo={repo} issue={issue} people={people} />}
        <article>
          <h3>
            <MessageSquare size={18} />
            Discussion
          </h3>
          {[...issue.comments, ...issue.reviews]
            .sort((a, b) => a.date.localeCompare(b.date))
            .map((c, i) => (
              <div className="comment" key={i}>
                <Avatar name={c.author} />
                <div>
                  <b>{c.author}</b> · {ago(c.date)}
                  {c.sha && c.state && (
                    <small>
                      {c.state.replaceAll('_', ' ')} ·{' '}
                      {c.sha === issue.headSha ? 'latest' : 'older commit'}
                    </small>
                  )}
                  <p>{c.body}</p>
                </div>
              </div>
            ))}
          {!issue.comments.length && !issue.reviews.length && <p>No comments yet.</p>}
        </article>
      </div>
    </div>
  );
}

function Preview({ repo, issue, people }: { repo: number; issue: Issue; people: Person[] }) {
  const [merger, who] = useState(people[0].login);
  const [approval, approve] = useState('');
  const query = new URLSearchParams({ merger });
  if (approval) query.set('approval', approval);
  const { data, failed } = useApi<{ problem: string }[]>(
    '/api/repos/' + repo + '/pulls/' + issue.number + '/preview?' + query,
  );
  const options = people.map((p) => ({ value: p.login, label: p.login + ' · ' + p.permission }));
  const label = (v: string) => options.find((o) => o.value === v)?.label || 'No new approval';
  const Icon = data?.length ? ShieldAlert : ShieldCheck;
  return (
    <article className="preview">
      <h3>Merge preview</h3>
      <p>Test the SQL rules without saving changes. Only reviews of the latest commit count.</p>
      <div className="fields">
        <div>
          <b>Merge as</b>
          <Choice label="Merge as" value={merger} change={who} options={options}>
            {label(merger)}
          </Choice>
        </div>
        <div>
          <b>Simulate approval</b>
          <Choice
            label="Simulate approval"
            value={approval}
            change={approve}
            options={[{ value: '', label: label('') }, ...options]}
          >
            {label(approval)}
          </Choice>
        </div>
      </div>
      <div aria-live="polite">
        {data ? (
          <div className={'result ' + (data.length ? 'blocked' : '')}>
            <h3>
              <Icon />
              {data.length ? 'Merge blocked' : 'Ready to merge'}
            </h3>
            {data.map((p) => (
              <p key={p.problem}>{p.problem[0].toUpperCase() + p.problem.slice(1)}.</p>
            ))}
          </div>
        ) : failed ? (
          'Could not check the merge.'
        ) : (
          'Checking…'
        )}
      </div>
    </article>
  );
}
