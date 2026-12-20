import { useEffect, useRef, useState, type CSSProperties } from 'react';
import {
  ArrowRightLeft,
  ChevronRight,
  CodeXml,
  FileText,
  GitBranch,
  GitCommitHorizontal,
  GitMerge,
  Search,
  Tag,
  X,
} from 'lucide-react';
import {
  ago,
  ancestors,
  lanes,
  short,
  stamp,
  useApi,
  type Commit,
  type Ref,
  type Comparison,
} from './data';
import { Avatar, Choice, CopyHash, Modal, Pill } from './widgets';

const colors = ['#7053ed', '#079e89', '#f18b30', '#3584df', '#dc5998'];
function Lines({
  rows,
  tracks,
  selected,
}: {
  rows: Commit[];
  tracks: Map<string, number>;
  selected: string;
}) {
  const indices = new Map(rows.map((c, i) => [c.sha, i]));
  const [narrow, setNarrow] = useState(false);
  useEffect(() => {
    const media = window.matchMedia('(max-width:580px)');
    const resize = () => setNarrow(media.matches);
    resize();
    media.addEventListener('change', resize);
    return () => media.removeEventListener('change', resize);
  }, []);
  const x = (id: string) => (narrow ? 14 + 13 * tracks.get(id)! : 24 + 23 * tracks.get(id)!);
  const y = (index: number) => index * 64 + 32;
  const color = (id: string) => colors[tracks.get(id)! % colors.length];
  return (
    <svg
      className="lines"
      aria-hidden
      width={56 + Math.max(0, ...tracks.values()) * 23}
      height={rows.length * 64}
    >
      {rows.map((row, i) =>
        row.parents.map((p, j) => {
          const end = indices.get(p.sha);
          if (end === undefined) return null;
          const a = x(row.sha),
            b = x(p.sha),
            top = y(i),
            bottom = y(end);
          const bend = j === 0 ? bottom - 42 : top;
          return (
            <path
              key={row.sha + p.sha}
              d={
                a === b
                  ? 'M ' + a + ' ' + top + ' V ' + bottom
                  : 'M ' +
                    a +
                    ' ' +
                    top +
                    ' V ' +
                    bend +
                    ' C ' +
                    a +
                    ' ' +
                    (bend + 24) +
                    ' ' +
                    b +
                    ' ' +
                    (bend + 18) +
                    ' ' +
                    b +
                    ' ' +
                    (bend + 42) +
                    ' V ' +
                    bottom
              }
              stroke={color(j === 0 ? row.sha : p.sha)}
              strokeWidth="2.6"
              fill="none"
            />
          );
        }),
      )}
      {rows.map((c, i) => (
        <g key={c.sha} transform={'translate(' + x(c.sha) + ',' + y(i) + ')'}>
          {c.sha === selected && <circle r="11" fill={color(c.sha)} opacity=".18" />}
          <circle
            r={narrow ? 4.5 : 5.6}
            strokeWidth="2.7"
            fill={c.parents.length > 1 ? 'white' : color(c.sha)}
            stroke={color(c.sha)}
          />
          {c.parents.length === 1 && <circle r="2" fill="white" />}
          {c.parents.length > 1 && <circle r="2.5" fill={color(c.sha)} />}
        </g>
      ))}
    </svg>
  );
}

type Props = {
  commits: Commit[];
  refs: Ref[];
  branch: string;
  choose: (name: string) => void;
  compare: () => void;
};
export function Graph({ commits, refs, branch, choose, compare }: Props) {
  const [search, setSearch] = useState('');
  const [focus, setFocus] = useState('');
  const [sql, setSql] = useState(false);
  const input = useRef<HTMLInputElement>(null);
  const right = useRef<HTMLElement>(null);
  const branches = refs.filter((r) => r.kind === 'branch');
  const tip = branches.find((r) => r.name === branch);
  const reachable = tip && ancestors(commits, tip.sha);
  const visible = commits.filter((c) => !reachable || reachable.has(c.sha));
  const rows = visible.filter((c) =>
    [c.message, c.sha, c.author, ...c.files.map((f) => f.path)]
      .join(' ')
      .toLowerCase()
      .includes(search.trim().toLowerCase()),
  );
  const active = rows.find((c) => c.sha === focus) || rows[0];
  const tracks = lanes(visible, tip ? [tip] : branches.slice(0, 1));
  const width = 53 + Math.max(1, ...tracks.values()) * 23;
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (
        e.key === '/' &&
        !document.querySelector('dialog[open]') &&
        document.activeElement !== input.current
      ) {
        e.preventDefault();
        input.current?.focus();
      }
    };
    document.addEventListener('keydown', key);
    return () => document.removeEventListener('keydown', key);
  }, []);
  function select(sha: string) {
    setFocus(sha);
    if (window.innerWidth <= 1000) right.current?.scrollIntoView({ block: 'start' });
  }
  function parent(sha: string) {
    setFocus(sha);
    setSearch('');
    requestAnimationFrame(() => document.getElementById(sha)?.scrollIntoView({ block: 'center' }));
  }
  return (
    <>
      <div className="heading">
        <div>
          <h1>Commit graph</h1>
          <div className="stats">
            <span>
              <GitCommitHorizontal />
              {commits.length} {commits.length === 1 ? 'commit' : 'commits'}
            </span>
            <i />
            <span>
              <GitBranch />
              {branches.length} {branches.length === 1 ? 'branch' : 'branches'}
            </span>
            <i />
            <span>
              <Tag />
              {refs.length - branches.length} {refs.length - branches.length === 1 ? 'tag' : 'tags'}
            </span>
          </div>
        </div>
        <div className="controls">
          <label className="search">
            <Search />
            <input
              ref={input}
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Search commits…"
              aria-label="Search commits"
            />
            {search ? (
              <button aria-label="Clear search" onClick={() => setSearch('')}>
                <X />
              </button>
            ) : (
              <kbd>/</kbd>
            )}
          </label>
          <Choice
            label="Filter branch"
            value={branch}
            options={['', ...branches.map((b) => b.name)].map((value) => ({
              value,
              label: value || 'All branches',
            }))}
            change={(v) => {
              choose(v);
              setFocus('');
            }}
          >
            <GitBranch />
            {branch || 'All branches'}
          </Choice>
          {branches.length > 1 && (
            <button className="primary" onClick={compare}>
              <ArrowRightLeft />
              Compare
            </button>
          )}
        </div>
      </div>
      {!active ? (
        <div className="card empty">
          No matching commits.
          <button
            className="link"
            onClick={() => {
              setSearch('');
              choose('');
            }}
          >
            Clear filters
          </button>
        </div>
      ) : (
        <div className="workspace">
          <div className="card history" style={{ '--laneWidth': width + 'px' } as CSSProperties}>
            <div className="grid head">
              <span>Graph</span>
              <span>Commit message</span>
              <span className="author">Author</span>
              <span className="when">Date</span>
              <span className="sha">SHA</span>
            </div>
            <div className="rows">
              <Lines rows={rows} tracks={tracks} selected={active.sha} />
              {rows.map((c) => (
                <button
                  key={c.sha}
                  id={c.sha}
                  className={'grid row ' + (active === c ? 'selected' : '')}
                  aria-pressed={active === c}
                  onClick={() => select(c.sha)}
                >
                  <span />
                  <span className="subject">
                    <span title={c.message}>{c.message}</span>
                    {refs
                      .filter((r) => r.sha === c.sha)
                      .map((r) => (
                        <Pill key={r.kind + r.name} item={r} lane={tracks.get(c.sha)!} />
                      ))}
                  </span>
                  <span className="author" title={c.author}>
                    <Avatar name={c.author} />
                    <span>{c.author.split(' ')[0]}</span>
                  </span>
                  <time className="when" title={stamp(c.date)}>
                    {ago(c.date)}
                  </time>
                  <code className="sha">{short(c.sha)}</code>
                </button>
              ))}
            </div>
          </div>
          <aside className="card details" ref={right}>
            <header className="section">
              <h2>
                <GitCommitHorizontal />
                Commit details
              </h2>
              <button className="sql" onClick={() => setSql(true)}>
                <CodeXml size={16} />
                View SQL
              </button>
            </header>
            <div className="info">
              <button
                className="link back"
                onClick={() => document.getElementById(active.sha)?.scrollIntoView({ block: 'center' })}
              >
                Back to selected commit
              </button>
              <h3>{active.message}</h3>
              <div className="by">
                <Avatar name={active.author} />
                <div>
                  <b>{active.author}</b>
                  <time>{stamp(active.date)}</time>
                </div>
              </div>
              <dl>
                <dt>Commit</dt>
                <dd>
                  <CopyHash sha={active.sha} />
                </dd>
                <dt>{active.parents.length > 1 ? 'Parents' : 'Parent'}</dt>
                <dd>
                  {active.parents.length
                    ? active.parents.map((p) => (
                        <button key={p.sha} className="link" onClick={() => parent(p.sha)}>
                          <code>{short(p.sha)}</code>
                          <ChevronRight size={14} />
                        </button>
                      ))
                    : 'Root commit'}
                </dd>
                <dt>Branches</dt>
                <dd>
                  {branches
                    .filter((r) => ancestors(commits, r.sha).has(active.sha))
                    .map((r) => (
                      <button key={r.name} onClick={() => choose(r.name)}>
                        <Pill item={r} lane={tracks.get(r.sha) ?? 0} />
                      </button>
                    ))}
                </dd>
              </dl>
            </div>
            <Changes commit={active} />
          </aside>
        </div>
      )}
      {sql && active && (
        <Modal title="Behind the commit" close={() => setSql(false)}>
          <p>
            The graph follows each commit’s parent links. A merge has two parents. The query below finds
            the files recorded for this commit in its repository network.
          </p>
          <pre>{`SELECT p.path, f.change_type,
       f.additions, f.deletions
FROM hosting.commits c
JOIN hosting.file_changes f
  ON f.commit_id = c.id
JOIN hosting.paths p
  ON p.id = f.path_id
WHERE c.network_id = @network_id
  AND c.sha = @sha
ORDER BY p.path;`}</pre>
          <p>
            Parameter <code>@sha</code>
          </p>
          <code className="full">{active.sha}</code>
          <p>
            The explorer reads this data through <code>hosting.explore</code>. File contents are outside
            the database model.
          </p>
        </Modal>
      )}
    </>
  );
}

function Changes({ commit }: { commit: Commit }) {
  const plus = commit.files.reduce((a, f) => a + (f.additions || 0), 0),
    minus = commit.files.reduce((a, f) => a + (f.deletions || 0), 0);
  return (
    <div className="changes">
      <div className="summary">
        <b>
          Files changed <small>{commit.files.length}</small>
        </b>
        <div>
          {plus + minus > 0 && (
            <>
              <strong>+{plus}</strong> <em>−{minus}</em>
            </>
          )}
        </div>
      </div>
      {!!(plus + minus) && (
        <div className="bar">
          <span style={{ width: (100 * plus) / (plus + minus) + '%' }} />
        </div>
      )}
      {commit.files.map((f) => (
        <div className="file" key={f.path}>
          <FileText size={16} />
          <code title={f.kind}>
            {f.oldPath ? f.oldPath + ' → ' : ''}
            {f.path}
          </code>
          {f.additions === undefined ? (
            'Binary'
          ) : (
            <>
              <strong>+{f.additions}</strong>
              <em>−{f.deletions}</em>
            </>
          )}
        </div>
      ))}
      {!commit.files.length && <p>No file changes recorded for this commit.</p>}
    </div>
  );
}

export function Compare({
  repo,
  branches,
  close,
  open,
}: {
  repo: number;
  branches: Ref[];
  close: () => void;
  open: (name: string) => void;
}) {
  const [base, setBase] = useState(branches[0].name);
  const [head, setHead] = useState(
    branches.find((r) => r.name === 'fix/thrust')?.name || branches[1].name,
  );
  const { data, failed } = useApi<Comparison>(
    '/api/repos/' + repo + '/compare?' + new URLSearchParams({ base, head }),
  );
  const options = branches.map((b) => ({ label: b.name, value: b.name }));
  return (
    <Modal title="Compare branches" close={close}>
      <div className="fields">
        {[base, head].map((v, i) => (
          <div key={i}>
            <b>{i ? 'Compare' : 'Base'}</b>
            <Choice
              label={i ? 'Compare' : 'Base'}
              value={v}
              options={options}
              change={i ? setHead : setBase}
            >
              <GitBranch />
              {v}
            </Choice>
          </div>
        ))}
      </div>
      {failed ? (
        <p>Could not compare branches. Try again.</p>
      ) : !data ? (
        <p>Comparing…</p>
      ) : (
        <>
          <h3>
            <GitMerge />
            {data.ahead.length} ahead, {data.behind} behind
          </h3>
          <p>
            SQL Server found{' '}
            {data.common ? 'a shared ancestor at ' + short(data.common) : 'no shared ancestor'} using{' '}
            <code>hosting.merge_base</code>.
          </p>
          {data.ahead.map((c) => (
            <p key={c.sha}>
              <code>{short(c.sha)}</code> {c.message}
            </p>
          ))}
          <button
            className="primary"
            onClick={() => {
              open(head);
              close();
            }}
          >
            View {head}
          </button>
        </>
      )}
    </Modal>
  );
}
