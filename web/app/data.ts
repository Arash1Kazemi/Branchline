import { useEffect, useState } from 'react';

export type Repo = {
  id: number;
  owner: string;
  name: string;
  description: string;
  visibility: string;
  defaultBranch: string;
};
export type Ref = { kind: 'branch' | 'tag'; name: string; sha: string };
export type Commit = {
  sha: string;
  message: string;
  author: string;
  date: string;
  parents: { sha: string }[];
  files: { path: string; oldPath?: string; kind: string; additions?: number; deletions?: number }[];
};
export type Person = {
  login: string;
  name: string;
  permission: string;
  ownsRepo: number;
  orgRole?: string;
  directGrant?: string;
  teams: { name: string; permission: string; inherited: number }[];
};
type Comment = { author: string; date: string; body: string; sha?: string; state?: string };
export type Issue = Comment & {
  number: number;
  kind: string;
  title: string;
  state: string;
  reason?: string;
  milestone?: string;
  base?: string;
  head?: string;
  headSha?: string;
  source?: number;
  labels: { name: string }[];
  comments: Comment[];
  reviews: (Comment & { sha: string; state: string })[];
};
export type Snapshot = {
  repos: Repo[];
  refs: Ref[];
  commits: Commit[];
  issues: Issue[];
  people: Person[];
};
export type Comparison = { common?: string; ahead: Pick<Commit, 'sha' | 'message'>[]; behind: number };

export function useApi<T>(url: string): { data?: T; failed?: boolean } {
  const [response, set] = useState<{ url: string; data?: T; failed?: boolean }>();
  useEffect(() => {
    const controller = new AbortController();
    fetch(url, { signal: controller.signal })
      .then((r) => {
        if (!r.ok) throw Error();
        return r.json();
      })
      .then((data) => set({ url, data }))
      .catch(() => {
        if (!controller.signal.aborted) set({ url, failed: true });
      });
    return () => controller.abort();
  }, [url]);
  return response?.url === url ? response : {};
}

export const short = (sha: string) => sha.slice(0, 7);
export const stamp = (date: string) =>
  new Date(date + 'Z').toLocaleString('en-US', {
    month: 'short',
    day: 'numeric',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
  });
export function ago(date: string) {
  const hours = Math.max(0, (Date.now() - Date.parse(date + 'Z')) / 3600000);
  if (hours < 1) return 'Just now';
  const n = hours < 24 ? Math.floor(hours) : Math.floor(hours / 24);
  return n + ' ' + (hours < 24 ? 'hour' : 'day') + (n === 1 ? '' : 's') + ' ago';
}

// Follow every parent, including both sides of merges.
export function ancestors(commits: Commit[], sha: string) {
  const byId = new Map(commits.map((c) => [c.sha, c]));
  const seen = new Set<string>();
  const stack = [sha];
  while (stack.length) {
    const id = stack.pop()!;
    if (seen.has(id)) continue;
    seen.add(id);
    byId.get(id)?.parents.forEach((p) => stack.push(p.sha));
  }
  return seen;
}

// Each first-parent chain keeps its own column, starting with the default branch.
export function lanes(commits: Commit[], refs: Ref[]) {
  const byId = new Map(commits.map((c) => [c.sha, c]));
  const lane = new Map<string, number>();
  let next = 0;
  for (const tip of [...refs, ...commits]) {
    let c = byId.get(tip.sha);
    if (!c || lane.has(c.sha)) continue;
    while (c && !lane.has(c.sha)) {
      lane.set(c.sha, next);
      c = byId.get(c.parents[0]?.sha);
    }
    next++;
  }
  return lane;
}
